# frozen_string_literal: true

require_relative "../asv_attachable_adapter"

module ActiveStorageValidations
  # ActiveStorageValidations::ASVAttachable
  #
  # Validator methods for analyzing attachable.
  #
  # An attachable is a file representation such as ActiveStorage::Blob,
  # ActionDispatch::Http::UploadedFile, Rack::Test::UploadedFile, Hash, String,
  # File or Pathname
  module ASVAttachable
    extend ActiveSupport::Concern

    private

    # Every file the record will keep is validated, on every validation, like
    # any Rails validator does: the pending attachment change, or the saved
    # files when there is none.
    def no_attachments_to_validate?(record, attribute)
      preload_saved_files(record, attribute)
      no_attachments?(record, attribute)
    end

    # Loads the saved files of a has_many_attached once for all its validators:
    # #attached? runs an EXISTS query per validator until they are loaded, and
    # each attachment queries its own blob.
    def preload_saved_files(record, attribute)
      return if record.new_record? || record.attachment_changes.key?(attribute.to_s)
      return unless many_attached?(record, attribute)

      ActiveRecord::Associations::Preloader.new(records: [ record ], associations: { "#{attribute}_attachments": :blob }).call
    end

    # Loop through the attachables to validate them. For a file attached since
    # the last save, the attachable is the only way to get the io that is
    # necessary to perform file analyses.
    #
    # +validation_options+ (flattened options, authorized ratios, …) are
    # computed once by the caller and passed to every +is_valid?+: Proc
    # options used to be evaluated again for each file (N+1 queries).
    #
    # A file that could not be analyzed is analyzed once per validation, not
    # once per validator (ASVAnalyzable#share_failed_analysis).
    def validate_files_from_metadata(record, attribute, metadata_keys, *validation_options)
      attachables_and_blobs(record, attribute).each do |attachable, blob|
        errors_count = record.errors.size
        metadata = begin
          metadata_for_validation(record, blob, attachable, metadata_keys)
        rescue ActiveStorage::FileNotFoundError
          add_attachment_missing_error(record, attribute, attachable)
          next
        end

        is_valid?(record, attribute, attachable, metadata, *validation_options)
        share_failed_analysis(record, blob, metadata_keys, errors_count)
      end
    end

    # Retrieve an array-like of attachables and blobs. Unlike its name suggests,
    # getting attachables from attachment_changes is not getting the changed
    # attachables but all attachables from the `has_many_attached` relation.
    # Without attachment change, the saved files are validated from their blob.
    # See #attach at: https://github.com/rails/rails/blob/main/activestorage/lib/active_storage/attached/many.rb
    #
    # Some file could be passed several times, we just need to perform the
    # analysis once on the file, therefore the use of #uniq.
    #
    # Files whose attachment is marked for destruction are skipped, like in
    # ASVActiveStorageable#attached_files: they will not remain after save.
    def attachables_and_blobs(record, attribute)
      changes = changes_for(record, attribute)

      return to_enum(:attachables_and_blobs, record, attribute) if changes.blank? || !block_given?

      doomed_blob_ids = blob_ids_marked_for_destruction(record, attribute)

      changed_attachables_and_blobs(changes).each do |attachable, blob|
        yield attachable, blob unless blob&.id && doomed_blob_ids.include?(blob.id)
      end
    end

    def changed_attachables_and_blobs(changes)
      case changes
      when ActiveStorage::Attached::Changes::CreateMany
        attachables = changes.attachables.map { |attachable| pending_upload_attachable(changes, attachable) }
        attachables.zip(changes.blobs).uniq { |attachable, blob| attachable_blob_key(attachable, blob) }
      when ActiveStorage::Attached::Changes::CreateOne then [ [ changes.attachable, changes.blob ] ]
      when ActiveStorage::Attached::Many then changes.filter_map(&:blob).uniq(&:id).map { |blob| [ blob, blob ] }
      else [ [ changes.blob, changes.blob ] ]
      end
    end

    # `Many#attach` hands the blobs of an earlier, unsaved `attach`
    # back as attachables: new records, not uploaded yet, so analyzing them
    # downloaded nothing (ActiveStorage::FileNotFoundError, attachment_missing).
    # The attachable each one was built from waits in `pending_uploads`.
    def pending_upload_attachable(changes, attachable)
      return attachable unless attachable.is_a?(ActiveStorage::Blob) && attachable.new_record?

      changes.pending_uploads.find { |upload| upload.blob.equal?(attachable) }&.attachable || attachable
    end

    def blob_ids_marked_for_destruction(record, attribute)
      Array.wrap(record.public_send(attribute))
        .select { |file| file.try(:marked_for_destruction?) }
        .map(&:blob_id)
    end

    def attachable_blob_key(attachable, blob)
      return [ :blob_id, blob.id ] if blob&.id

      [ :attachable, attachable.object_id ]
    end

    def changes_for(record, attribute)
      record.attachment_changes[attribute.to_s].presence || record.public_send(attribute)
    end

    def many_attached?(record, attribute)
      record.public_send(attribute).is_a?(ActiveStorage::Attached::Many)
    end

    def full_attachable_content_type(attachable)
      wrap_attachable(attachable).content_type
    end

    # Retrieve the declared content_type from attachable without potential mime
    # type parameters (e.g. 'application/x-rar-compressed;version=5')
    def attachable_content_type(attachable)
      declared_content_type = full_attachable_content_type(attachable)

      (declared_content_type && content_type_without_parameters(declared_content_type)) ||
        marcel_content_type_from_filename(attachable)
    end

    # Remove the potential mime type parameters from the content_type (e.g.
    # 'application/x-rar-compressed;version=5')
    def content_type_without_parameters(content_type)
      content_type && content_type.downcase.split(/[;,\s]/, 2).first
    end

    def attachable_filename(attachable)
      wrap_attachable(attachable).filename
    end

    def wrap_attachable(attachable)
      ASVAttachableAdapter.wrap(attachable)
    end

    # Retrieve the content_type from the file name only
    def marcel_content_type_from_filename(attachable)
      Marcel::MimeType.for(name: attachable_filename(attachable).to_s)
    end

    # Add a media metadata missing error when metadata is missing.
    def add_media_metadata_missing_error(record, attribute, attachable, already_set_errors_options = nil)
      errors_options = already_set_errors_options || initialize_error_options(options, attachable)
      add_error(record, attribute, :media_metadata_missing, **errors_options)
    end

    # Add an attachment missing error when an ActiveStorage::FileNotFoundError
    # is raised.
    def add_attachment_missing_error(record, attribute, attachable, already_set_errors_options = nil)
      errors_options = already_set_errors_options || initialize_error_options(options, attachable)
      add_error(record, attribute, :attachment_missing, **errors_options)
    end
  end
end
